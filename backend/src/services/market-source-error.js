export class MarketSourceNotConfigured extends Error {
  constructor(provider) {
    super(`Nguồn dữ liệu ${provider} chưa được kết nối.`);
    this.code = 'market_source_not_configured';
    this.status = 503;
  }
}
